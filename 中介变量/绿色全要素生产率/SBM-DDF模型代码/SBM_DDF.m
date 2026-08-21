
%% 这是函数，不要运行这个文件
% 更新时间：2022-7-22
% 更多信息请关注B站：韭零后博士生
%%

function [S, w, js] = SBM_DDF(X,Y,Z,fx)
[m,n]=size(X); %m为投入指标个数，n是样本量
s=size(Y,1); %s为期望产出个数
q=size(Z,1); %q为非期望产出个数

% 默认方向向量
gx = X'; gy = Y'; gz = Z';

if fx == 1
    gx1 = max(X')-min(X'); 
    gy1 = max(Y')-min(Y');
    gz1 = max(Z')-min(Z');
    for i = 1:n
       gx(i,:) = gx1;
       gy(i,:) = gy1;
       gz(i,:) = gz1;
    end
end


D=1./(m*gx);
E=1./((s+q)*gy);
F=1./((s+q)*gz);
A=[];b=[];
LB=zeros(n+m+s+q,1);UB=[];
S=zeros(n,1);
for i=1:n
    f=-[zeros(1,n) D(i,:) E(i,:) F(i,:)]/2;
    Aeq=[X eye(m) zeros(m,s+q)
         Y zeros(s,m) -eye(s) zeros(s,q) 
         Z zeros(q,m) zeros(q,s) eye(q)
         ones(1,n) zeros(1,m+s+q)];
    beq=[X(:,i);Y(:,i);Z(:,i);1];
    [w(:,i), S(i)]=linprog(f,A,b,Aeq,beq,LB,UB);
end
S=-S;
w;
js = [gx gy gz];
end





