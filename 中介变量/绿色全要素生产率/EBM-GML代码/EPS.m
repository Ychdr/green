
% 更新时间：2022-10-14
% 编写软件：matlab R2021b
% 更多信息请关注B站：韭霖博士生

function [eps, Wx] = EPS(proj)

[n,m]=size(proj);

if m==1
    eps=0;
    Wx=zeros(1,m);
else 
    D=zeros(m);
for i=1:m
      for j=1:m
c1=log(proj(:,i)./proj(:,j));
c1_a=mean(c1);
c_max=max(c1);c_min=min(c1);
if c_max-c_min>0.0001
D(i,j)= sum(abs(c1-c1_a))./(c_max-c_min)./n;
 else
D(i,j)=0;
end
S(i,j)=1-2*D(i,j);
if S(i,j)<0.0001
    S(i,j)=0;
end
    
      end
end
[w,p] = eig(S);
[d,ind] = sort(diag(p),'descend');
Vs = w(:,ind(1))';
eps=(m-d(1))/(m-1);
if abs(eps-1)<0.0001
    Wx=0.5*ones(1,m);
else
    Wx=Vs./sum(Vs);
end
end
end


