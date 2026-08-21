
% 更新时间：2022-10-14
% 编写软件：matlab R2021b
% 更多信息请关注B站：韭霖博士生

function [theta, v] = EBM_f(X,Y,Z)
[m,n]=size(X);
s=size(Y,1);
q=size(Z,1);
[p_x, p_y, p_z] = De_sbm(X,Y,Z);
[eps_x, Wx] = EPS(p_x);
[eps_y, Wy] = EPS(p_y);
[eps_z, Wz] = EPS(p_z);

D=repmat(Wx,n,1).*(1./X')*eps_x;
E=repmat(Wy,n,1).*(1./Y')*eps_y;
F=repmat(Wz,n,1).*(1./Z')*eps_z;

LB=zeros(n+m+s+q+2,1);UB=[];
theta=zeros(n,1);
v=zeros(n+m+s+q+2,n);
A=[zeros(1,n+m+s+q) 1 0];
b=[1];
for i=1:n
f=[zeros(1,n) -D(i,:) zeros(1,s+q) 1 0]; 

Aeq=[X eye(m) zeros(m,s+q)   -X(:,i) zeros(m,1)
    Y  zeros(s,m) -eye(s)  zeros(s,q) zeros(s,1)  -Y(:,i)
    Z  zeros(q,m+s)   eye(q) zeros(q,1)  -Z(:,i) 
    zeros(1,n+m)  E(i,:) F(i,:) 0 1
    ];
beq=[zeros(m+s+q,1);1];

[v(:,i), theta(i)]=linprog(f,A,b,Aeq,beq,LB,UB);
end

end


